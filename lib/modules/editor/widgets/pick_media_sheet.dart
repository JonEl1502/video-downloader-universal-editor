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

/// Where a picked source is going, said in the words the timeline uses.
///
/// The four directions are the whole grammar of adding something: two of them
/// extend the piece in time, two of them stack it in space. The sheet says
/// which one is happening so the choice is made once, before the picker
/// opens, rather than argued about afterwards.
enum AddSide {
  /// In front of this clip in the running order — the piece gets longer.
  before,

  /// After this clip in the running order.
  after,

  /// Floating over this clip, on top of anything else already there.
  above,

  /// Floating over this clip, behind anything else already there.
  behind;

  String get title => switch (this) {
    AddSide.before => 'Add before',
    AddSide.after => 'Add after',
    AddSide.above => 'Add on top',
    AddSide.behind => 'Add behind',
  };

  String get hint => switch (this) {
    AddSide.before => 'Plays first, then this clip. The piece gets longer.',
    AddSide.after => 'Plays once this clip is done. The piece gets longer.',
    AddSide.above => 'Floats over this clip, in front of anything else.',
    AddSide.behind => 'Floats over this clip, behind anything else.',
  };

  /// Extends the running order rather than stacking on the canvas.
  bool get isInline => this == AddSide.before || this == AddSide.after;
}

/// Pick one thing from the library — that is the whole job.
///
/// The role is settled before this opens, by the button that opened it, so
/// the sheet says what is about to happen and then just lists things. Asking
/// what to bring in and what it should do at the same time is what the panel
/// used to do, and it made the second question a row of unlabelled icons.
class PickMediaSheet extends StatelessWidget {
  const PickMediaSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.onPick,
    this.videoOnly = false,
  });

  /// What is about to happen, said before the list rather than after it.
  final String title;
  final String hint;

  final ValueChanged<LibraryItem> onPick;

  /// Set where a still would make no sense.
  final bool videoOnly;

  static Future<void> show({
    required String title,
    required String hint,
    required ValueChanged<LibraryItem> onPick,
    bool videoOnly = false,
  }) => Get.bottomSheet<void>(
    PickMediaSheet(
      title: title,
      hint: hint,
      onPick: onPick,
      videoOnly: videoOnly,
    ),
    isScrollControlled: true,
    barrierColor: AppColors.sheetScrim,
  );

  /// The four directions around a clip on the track.
  static Future<void> forSide({
    required AddSide side,
    required ValueChanged<LibraryItem> onPick,
  }) => show(title: side.title, hint: side.hint, onPick: onPick);

  @override
  Widget build(BuildContext context) {
    final library = Get.find<LibraryService>();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Obx(() {
        final items = library.items
            .where((i) => !videoOnly || i.kind == MediaKind.video)
            .toList();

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
            const SizedBox(height: 16),
            Text(title, style: AppTextStyles.sheetTitle),
            const SizedBox(height: 3),
            Text(
              hint,
              style: AppTextStyles.sans(
                size: 11.5,
                height: 1.35,
                color: AppColors.textGhost,
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  videoOnly
                      ? 'No videos saved yet — download one first.'
                      : 'Nothing saved yet — download something first.',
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
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _Row(
                    item: items[i],
                    onTap: () {
                      Get.back<void>();
                      onPick(items[i]);
                    },
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.onTap});

  final LibraryItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = item.duration;

    return Tappable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Row(
          children: [
            PosterImage(
              posterPath: item.posterPath,
              gradient: item.thumb,
              width: 44,
              height: 44,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (item.kind == MediaKind.photo)
                        'Photo'
                      else if (duration != null)
                        Formatters.duration(duration),
                      Formatters.bytes(item.sizeBytes),
                    ].join(' · '),
                    style: AppTextStyles.metaTiny,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.add, size: 17, color: AppColors.textDim3),
          ],
        ),
      ),
    );
  }
}

/// Which side, asked on its own.
///
/// The four `+` buttons on a held clip say it by where they are, which is the
/// better way — but a clip can be too narrow to carry them, so the panel's
/// Add chip asks the same question in words.
class AddSideSheet extends StatelessWidget {
  const AddSideSheet({super.key, required this.onPick});

  final ValueChanged<AddSide> onPick;

  static Future<void> show({required ValueChanged<AddSide> onPick}) =>
      Get.bottomSheet<void>(
        AddSideSheet(onPick: onPick),
        barrierColor: AppColors.sheetScrim,
      );

  static const Map<AddSide, IconData> _icons = {
    AddSide.before: Icons.keyboard_arrow_left,
    AddSide.after: Icons.keyboard_arrow_right,
    AddSide.above: Icons.keyboard_arrow_up,
    AddSide.behind: Icons.keyboard_arrow_down,
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      16 + MediaQuery.paddingOf(context).bottom,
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
        Text('Add to this clip', style: AppTextStyles.sheetTitle),
        const SizedBox(height: 3),
        Text(
          'Before and after make the piece longer. On top and behind stack '
          'over it.',
          style: AppTextStyles.sans(
            size: 11.5,
            height: 1.35,
            color: AppColors.textGhost,
          ),
        ),
        const SizedBox(height: 14),
        for (final side in AddSide.values) ...[
          Tappable(
            onTap: () {
              Get.back<void>();
              onPick(side);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    _icons[side] ?? Icons.add,
                    size: 17,
                    color: AppColors.textDim3,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(side.title, style: AppTextStyles.cardTitle),
                        const SizedBox(height: 2),
                        Text(side.hint, style: AppTextStyles.metaTiny),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
