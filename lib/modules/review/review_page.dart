import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/empty_state.dart';
import '../../app/widgets/tappable.dart';
import '../../core/utils/formatters.dart';
import '../editor/look_filters.dart';
import '../export/export_sheet.dart';
import 'review_controller.dart';

/// The last look before rendering.
///
/// Everything here is the finished piece rather than the working file: it
/// plays the running order end to end, at the export's canvas and grade, and
/// says in one line exactly what is about to be produced.
class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ReviewController>();

    return Scaffold(
      backgroundColor: AppColors.editorBackground,
      body: SafeArea(
        child: Obx(() {
          final error = c.loadError.value;
          if (error != null) {
            return Column(
              children: [
                _Header(controller: c),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: EmptyState(
                      title: 'Cannot play this',
                      body: error,
                      actionLabel: 'Back to the edit',
                      onAction: c.back,
                    ),
                  ),
                ),
              ],
            );
          }

          return Column(
            children: [
              _Header(controller: c),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(child: _Stage(controller: c)),
                ),
              ),
              _Transport(controller: c),
              _Summary(controller: c),
            ],
          );
        }),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({required this.controller});

  final ReviewController controller;

  /// The export canvas, as a width/height ratio.
  double get _aspect {
    final (width, height) = controller.project.canvas;
    return width / height;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    // The reads have to happen in here, not in the page's Obx around this
    // widget: constructing a widget observes nothing, so this used to be
    // built once — while the players were still opening — and never again.
    // The piece then played its sound behind a spinner that had no way of
    // learning it was ready.
    final player = controller.player;
    final still = controller.stillPath;
    final filter = lookFilter(controller.project.look);

    Widget frame = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: _aspect,
        child: Container(
          color: Colors.black,
          child: still != null && controller.isReady.value
              // A picture in the running order is held, not played; the
              // encoder crops it to the canvas, so this does too.
              ? Image.file(File(still), fit: BoxFit.cover)
              : player == null || !controller.isReady.value
              ? const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 1.8),
                  ),
                )
              // The encoder fills the canvas and crops the overflow; the same
              // shape here means what is reviewed is what renders.
              : FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: player.value.size.width,
                    height: player.value.size.height,
                    child: VideoPlayer(player),
                  ),
                ),
        ),
      ),
    );

    if (filter != null) {
      frame = ColorFiltered(colorFilter: filter, child: frame);
    }

    return Tappable(onTap: controller.togglePlay, child: frame);
  });
}

class _Transport extends StatelessWidget {
  const _Transport({required this.controller});

  final ReviewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final blocks = controller.order;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Tappable(
                onTap: controller.togglePlay,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.textPrimary.withValues(alpha: 0.09),
                  ),
                  child: Icon(
                    controller.playing.value ? Icons.pause : Icons.play_arrow,
                    size: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${Formatters.timecode(controller.elapsed.value)} / '
                '${Formatters.timecode(controller.total)}',
                style: AppTextStyles.mono(size: 11, color: AppColors.textFaint),
              ),
              const Spacer(),
              Text(
                'BLOCK ${controller.blockIndex.value + 1}/${blocks.length}',
                style: AppTextStyles.mono(size: 10, color: AppColors.textFaint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // One bar per block, sized by its share of the running time: tapping
          // one jumps there, which is the only scrub that still means
          // something once a moment appears twice.
          SizedBox(
            height: 20,
            child: Row(
              children: [
                for (var i = 0; i < blocks.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: blocks[i].length.inMilliseconds.clamp(1, 1 << 30),
                    child: Tappable(
                      onTap: () => controller.goToBlock(i),
                      child: Container(
                        decoration: BoxDecoration(
                          color: i == controller.blockIndex.value
                              ? AppColors.accent
                              : AppColors.textPrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  });
}

class _Summary extends StatelessWidget {
  const _Summary({required this.controller});

  final ReviewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final project = controller.project;
    final blocks = controller.order.length;
    final layers = project.layers.length;

    final facts = <String>[
      '${Formatters.timecode(project.outputDuration)} out',
      project.ratio,
      '$blocks ${blocks == 1 ? 'block' : 'blocks'}',
      if (layers > 0) '$layers ${layers == 1 ? 'layer' : 'layers'}',
      if (project.speed != 1.0) '${project.speed}×',
      if (project.look != 'Neutral') project.look,
      if (project.muted) 'muted',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            facts.join(' · '),
            style: AppTextStyles.mono(size: 10.5, color: AppColors.textFaint),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Tappable(
                  onTap: controller.back,
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      'Keep editing',
                      style: AppTextStyles.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: AppColors.textDim3,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Tappable(
                  onTap: () async {
                    await controller.pauseForSheet();
                    await ExportSheet.show();
                  },
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(
                      'Export',
                      style: AppTextStyles.sans(
                        size: 13,
                        weight: FontWeight.w700,
                        color: AppColors.onAccent,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  });
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final ReviewController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
    child: Row(
      children: [
        Tappable(
          onTap: controller.back,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left, size: 18, color: AppColors.textDim3),
              const SizedBox(width: 2),
              Text(
                'Edit',
                style: AppTextStyles.buttonQuiet.copyWith(
                  color: AppColors.textDim3,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Text(
            'REVIEW',
            textAlign: TextAlign.center,
            style: AppTextStyles.editorEyebrow,
          ),
        ),
        const SizedBox(width: 52),
      ],
    ),
  );
}
